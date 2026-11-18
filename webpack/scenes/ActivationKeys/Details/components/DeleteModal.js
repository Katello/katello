import React from 'react';
import {
  useDispatch,
} from 'react-redux';
import PropTypes from 'prop-types';
import { noop } from 'foremanReact/common/helpers';
import { translate as __ } from 'foremanReact/common/I18n';
import {
  Button,
  Icon,
  Title,
  Flex,
} from '@patternfly/react-core';
import {
  Modal,
  ModalVariant,
} from '@patternfly/react-core/deprecated';
import { ExclamationTriangleIcon } from '@patternfly/react-icons';
import { deleteActivationKey } from '../ActivationKeyActions';

const DeleteModal = ({ isModalOpen, handleModalToggle, akId }) => {
  const dispatch = useDispatch();

  const handleDelete = () => {
    dispatch(deleteActivationKey(akId));
    handleModalToggle();
    window.location.replace('/activation_keys');
  };

  return (
    <Modal
      ouiaId="ak-delete-modal"
      variant={ModalVariant.small}
      title={[
        <Flex key="delete-modal-header">
          <Icon status="warning" key="exclamation-triangle">
            <ExclamationTriangleIcon />
          </Icon>
          <Title ouiaId="ak-delete-header" key="delete-ak-title" headingLevel="h5" size="2xl">
            {__('Delete activation key?')}
          </Title>
        </Flex>,
      ]}
      isOpen={isModalOpen}
      onClose={handleModalToggle}
      actions={[
        <Button ouiaId="delete-button" key="delete" variant="danger" onClick={handleDelete}>
          {__('Delete')}
        </Button>,
        <Button ouiaId="cancel-button" key="cancel" variant="link" onClick={handleModalToggle}>
          {__('Cancel')}
        </Button>,
      ]}
    >
      {__('Activation Key will no longer be available for use. This operation cannot be undone.')}
    </Modal>
  );
};


DeleteModal.propTypes = {
  isModalOpen: PropTypes.bool,
  handleModalToggle: PropTypes.func,
  akId: PropTypes.string.isRequired,
};

DeleteModal.defaultProps = {
  isModalOpen: false,
  handleModalToggle: noop,
};

export default DeleteModal;
