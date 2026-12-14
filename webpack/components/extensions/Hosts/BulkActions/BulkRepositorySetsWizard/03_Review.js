import React, { useContext } from 'react';
import {
  Badge,
  Button,
  Flex,
  FlexItem,
  Content,
  ContentVariants,
  Grid,
  GridItem,
  useWizardContext,
} from '@patternfly/react-core';
import { translate as __ } from 'foremanReact/common/I18n';
import { BulkRepositorySetsWizardContext } from './BulkRepositorySetsWizard';
import { dropdownValues } from './01_BulkRepositorySetsTable';

export const BulkRepositorySetsReview = () => {
  const { goToStepById } = useWizardContext();
  const {
    pendingOverrides,
  } = useContext(BulkRepositorySetsWizardContext);
  const overridesEntries = Object.entries(pendingOverrides);
  const overridesTexts = overridesEntries
    .filter(([_repoLabel, value]) => Number(value) !== 0)
    .map(([repoLabel, value]) => [repoLabel, dropdownValues[value]]);

  return (
    <>
      <Content component={ContentVariants.h3} ouiaId="bulk-repo-sets-wizard-review-header">
        {__('Review')}
      </Content>
      <Content component={ContentVariants.p} ouiaId="bulk-repo-sets-wizard-review-description">
        {__('Review and then click \'Set content overrides.\' Status will be changed for the selected repository sets on the selected hosts.')}
      </Content>
      <Grid>
        <GridItem span={8}>
          <Flex>
            <FlexItem>
              <Content component={ContentVariants.h4} ouiaId="bulk-repo-sets-wizard-review-header">
                <strong>{__('Changed status')}</strong>
              </Content>
            </FlexItem>
            <FlexItem>
              <Badge isRead>
                {overridesTexts.length}
              </Badge>
            </FlexItem>
          </Flex>
        </GridItem>
        <GridItem span={4}>
          <Content component={ContentVariants.p} ouiaId="brsw-review-step-edit-wrapper">
            <Button variant="link" onClick={() => goToStepById('brsw-step-1')} ouiaId="brsw-review-step-edit-btn">
              {__('Edit')}
            </Button>
          </Content>
        </GridItem>
        {overridesTexts.map(([repoLabel, actionText]) => (
          <React.Fragment key={repoLabel}>
            <GridItem span={8}>
              <Content component={ContentVariants.p} ouiaId="brsw-review-step-repo-label">
                {repoLabel}
              </Content>
            </GridItem>
            <GridItem span={4}>
              <Content component={ContentVariants.p} ouiaId="brsw-review-step-action-text">
                {actionText}
              </Content>
            </GridItem>
          </React.Fragment>
        ))}
      </Grid>
    </>
  );
};

export default BulkRepositorySetsReview;
