import React from 'react';
import { translate as __ } from 'foremanReact/common/I18n';
import { Grid, GridItem, Content, ContentVariants } from '@patternfly/react-core';
import ACSTable from './MainTable/ACSTable';

const ACSIndexPage = () => (
  <>
    <Grid className="margin-24">
      <GridItem span={12}>
        <Content
          ouiaId="acs-text"
          component={ContentVariants.h1}
        >
          {__('Alternate Content Sources')}
        </Content>
      </GridItem>
    </Grid>
    <Grid>
      <GridItem span={12}>
        <ACSTable />
      </GridItem>
    </Grid>
  </>
);

export default ACSIndexPage;
